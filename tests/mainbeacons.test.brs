' Roku's dialog and launch beacons, run: MainScene's onAsking, endDialogBeacon and onLiveRendered, cut from the compiled scene (#395).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' A node that asks: only isSameNode is read of it.
function asker(name as string) as object
    return { name: name, isSameNode: function(other as object) as boolean
            return other.name = m.name
        end function }
end function

sub asking(who as object, on as boolean)
    m.who = who
    m.on = on
    onAsking({ getRoSGNode: function() as object
            return GetGlobalAA().who
        end function, getData: function() as boolean
            return GetGlobalAA().on
        end function })
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.signin = asker("signin")
    m.signedIn = asker("signedIn")
    picker = asker("picker")
    m.askers = {}
    m.dialogOpen = false
    m.launchSignalled = false
    m.live = { rendered: false }
    m.top = { sent: [], signalBeacon: sub(name)
            m.sent.push(name)
        end sub }

    asking(m.signin, true)
    asking(picker, true)
    asking(m.signin, false)
    check("one pair opens with the first screen asking and stays while another asks", m.top.sent.join(",") = "AppDialogInitiate")
    asking(picker, false)
    check("and completes with the last", m.top.sent.join(",") = "AppDialogInitiate,AppDialogComplete")

    onLiveRendered()
    check("no launch beacon before the live screen is drawn", m.top.sent.count() = 2)
    asking(m.signedIn, true)
    m.live.rendered = true
    onLiveRendered()
    check("the launch beacon closes an open pair first", m.top.sent.join(",") = "AppDialogInitiate,AppDialogComplete,AppDialogInitiate,AppDialogComplete,AppLaunchComplete")
    onLiveRendered()
    asking(m.signin, true)
    check("after it, no more beacons", m.top.sent.count() = 5)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
