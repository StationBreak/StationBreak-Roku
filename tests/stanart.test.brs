' StanArt's sign-off and clock, run: the compiled component script with its nodes and the clock stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub frame(shown as boolean, width as integer)
    m.top.visible = shown
    m.top.width = width
    onFrame()
end sub

' A node that keeps what is observed on it.
function fakeNode() as object
    return { observed: {}, text: "", observeField: sub(field, handler)
            m.observed[field] = handler
        end sub, observeFieldScoped: sub(field, handler)
            m.observed[field] = handler
        end sub }
end function

sub main()
    m.total = 0
    m.failed = 0
    m.top = fakeNode()
    m.top.nodes = { signOff: fakeNode(), clock: fakeNode(), clockTick: fakeNode() }
    m.top.findNode = function(id)
        return m.nodes[id]
    end function
    init()
    check("showing and resizing redraw the corner, and the tick reads the time", m.top.observed["visible"] = "onFrame" and m.top.observed["width"] = "onFrame" and m.clockTick.observed["fire"] = "showTime" and m.signOff.text = "StationBreak")
    m.top = { visible: false, width: 0 }
    m.signOff = { visible: false }
    m.clock = { visible: false, text: "" }
    m.clockTick = { control: "" }
    m.now = { log: [], mark: sub()
            m.log.push("mark")
        end sub, toLocalTime: sub()
            m.log.push("local")
        end sub, asTimeStringLoc: function(format as string) as string
            m.log.push(format)
            return "11:25 pm"
        end function }
    frame(true, 1920)
    check("the full screen has the sign-off and the time", m.signOff.visible and m.clock.visible and m.clock.text = "11:25 pm" and m.clockTick.control = "start")
    showTime()
    check("each reading is marked afresh before it is made local", m.now.log.join(",") = "mark,local,short,mark,local,short")
    frame(true, 640)
    check("the guide's corner window has neither, and the clock stops", not m.signOff.visible and not m.clock.visible and m.clockTick.control = "stop")
    frame(false, 1920)
    check("hidden, it stays stopped", not m.clock.visible and m.clockTick.control = "stop")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
