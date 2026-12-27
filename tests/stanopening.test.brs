' The opening at launch, run: the compiled component script with its nodes and the clock stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function at(seconds as float) as object
    m.clock.ms = int(seconds * 1000)
    onTick()
    return m
end function

sub main()
    m.total = 0
    m.failed = 0
    under = { focused: false, focusedChild: invalid, setFocus: sub(on)
            m.focused = on
        end sub }
    m.parent = { removed: 0, removeChild: sub(node)
            m.removed = m.removed + 1
        end sub }
    m.top = { play: true, opacity: 1.0, mine: false, parent: m.parent, scene: under, getScene: function()
            return m.scene
        end function, setFocus: sub(on)
            m.mine = on
        end sub, hasFocus: function()
            return m.mine
        end function, getParent: function()
            return m.parent
        end function }
    for each name in ["shadow", "legLeft", "legRight", "feet", "body", "tagline"]
        m[name + "Node"] = {}
    end for
    for each name in ["station", "break"]
        m[name + "Node"] = { boundingRect: function()
                return { width: 400 }
            end function }
    end for
    m.tickNode = { control: "" }
    m.clock = { ms: 0, mark: sub()
            m.ms = 0
        end sub, totalMilliseconds: function()
            return m.ms
        end function }
    m.leaving = -1
    onPlay()
    check("it takes the focus and starts dozing, sitting down", m.top.mine and m.tickNode.control = "start" and m.bodyNode.uri = "pkg:/images/stan/opening-doze.png" and m.legLeftNode.height = 0)
    check("the two words sit either side of the middle", m.stationNode.translation[0] = 540 and m.breakNode.translation[0] = 980 and m.stationNode.opacity = 0)
    at(0.8)
    check("he wakes", m.bodyNode.uri = "pkg:/images/stan/opening-awake.png")
    at(2.0)
    check("stands on long legs, waving, his feet where they were", left(m.bodyNode.uri, 29) = "pkg:/images/stan/opening-wave" and abs(m.legLeftNode.height - 96) < 0.01 and abs(m.legLeftNode.translation[1] + m.legLeftNode.height - 626) < 0.01)
    check("the name is in, the tagline still to come", m.stationNode.opacity = 1 and m.breakNode.opacity = 1 and m.taglineNode.opacity = 0 and abs(m.stationNode.translation[1] - 740) < 0.01)
    at(2.75)
    check("after 2.6 s it fades", abs(m.top.opacity - 0.5) < 0.01 and m.parent.removed = 0)
    at(2.95)
    check("then goes, giving the focus back", m.parent.removed = 1 and m.tickNode.control = "stop" and under.focused)

    m.leaving = -1
    m.clock.ms = 500
    check("a key is taken and starts the fade at once", onKeyEvent("OK", true) and abs(m.leaving - 0.5) < 0.001)
    under.focused = false
    m.top.mine = false
    at(0.9)
    check("a screen that took the focus meanwhile keeps it", m.parent.removed = 2 and not under.focused)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
